import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/identity/identity_providers.dart';
import '../../../core/widgets/lexivora_logo.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../auth/application/auth_providers.dart';
import '../../onboarding/application/onboarding_controller.dart';

/// Exact Articulation splash design tokens.
abstract final class ArticulationSplashColors {
  static const Color warmIvory = Color(0xFFF5F3ED);
  static const Color forestGreen = Color(0xFF52745A);
  static const Color primaryText = Color(0xFF252922);
  static const Color champagneBeige = Color(0xFFD9BFA3);
  static const Color mutedText = Color(0xFF656B60);
}

/// Minimal, clearly visible animated splash screen with seamless Warm Ivory
/// handoff from the native launch screen.
///
/// Choreography (1400 ms total, started strictly after the first painted frame
/// so cold-start engine initialization never swallows the animation):
/// 1. Warm Ivory background appears immediately.
/// 2. Logo fades in (`0.0 -> 1.0`) and scales gently (`0.85 -> 1.0`).
/// 3. Thin forest-green circular stroke draws clockwise around the logo.
/// 4. Subtle champagne-beige book/speech arc accents reveal smoothly.
/// 5. "Articulation" fades in while moving slightly upward.
/// 6. "English Vocabulary & Speaking Practice" fades in gently afterward.
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key, this.transitionDelay = AppMotion.splashDelay});

  final Duration transitionDelay;

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _logoOpacity;
  late final Animation<double> _logoScale;
  late final Animation<double> _ringProgress;
  late final Animation<double> _detailReveal;
  late final Animation<double> _titleOpacity;
  late final Animation<Offset> _titleOffset;
  late final Animation<double> _subtitleOpacity;
  late final Animation<Offset> _subtitleOffset;

  Timer? _reducedMotionTimer;
  bool _started = false;
  bool _navigated = false;
  bool _disposed = false;
  bool _reducedMotionActive = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: widget.transitionDelay,
    );

    _logoOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.0, 0.45, curve: Curves.easeOutCubic),
    );
    _logoScale = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.48, curve: Curves.easeOutCubic),
      ),
    );
    _ringProgress = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.12, 0.68, curve: Curves.easeOutCubic),
    );
    _detailReveal = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.28, 0.78, curve: Curves.easeOutCubic),
    );
    _titleOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.40, 0.76, curve: Curves.easeOutCubic),
    );
    _titleOffset = Tween<Offset>(begin: const Offset(0, 14), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.40, 0.76, curve: Curves.easeOutCubic),
          ),
        );
    _subtitleOpacity = CurvedAnimation(
      parent: _controller,
      curve: const Interval(0.60, 0.95, curve: Curves.easeOutCubic),
    );
    _subtitleOffset = Tween<Offset>(begin: const Offset(0, 8), end: Offset.zero)
        .animate(
          CurvedAnimation(
            parent: _controller,
            curve: const Interval(0.60, 0.95, curve: Curves.easeOutCubic),
          ),
        );

    _controller.addStatusListener(_handleAnimationStatus);
  }

  void _handleAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed && !_reducedMotionActive) {
      _navigateNext();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;

    // Warm the bitmap cache without blocking frame 0.
    unawaited(precacheImage(const AssetImage(LexivoraMark.assetPath), context));

    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    if (disableAnimations) {
      _reducedMotionActive = true;
      _controller.value = 1.0;
      _reducedMotionTimer = Timer(
        const Duration(milliseconds: 120),
        _navigateNext,
      );
      return;
    }

    // Start the choreography strictly after the first frame is presented so
    // cold-start native splash handoff never consumes the animation.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_disposed || !mounted) return;
      _controller.forward();
    });
  }

  void _navigateNext() {
    if (_disposed || !mounted || _navigated) return;
    _navigated = true;

    final authState = ref.read(authControllerProvider);
    if (authState.isSignedIn) {
      context.go(AppRoutes.today);
      return;
    }
    final rawPrefs = ref.read(rawSharedPreferencesProvider);
    final activeIdentity = ref.read(activeIdentityProvider);
    if (rawPrefs != null && activeIdentity == null) {
      context.go(AppRoutes.authEntry);
      return;
    }
    final hasCompleted = ref.read(hasCompletedOnboardingProvider);
    context.go(hasCompleted ? AppRoutes.today : AppRoutes.onboarding);
  }

  @override
  void dispose() {
    _disposed = true;
    _reducedMotionTimer?.cancel();
    _controller.removeStatusListener(_handleAnimationStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      backgroundColor: ArticulationSplashColors.warmIvory,
      body: ResponsivePage(
        child: Center(
          child: AnimatedBuilder(
            animation: _controller,
            builder: (context, child) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 164,
                    height: 164,
                    child: Stack(
                      alignment: Alignment.center,
                      children: [
                        CustomPaint(
                          key: const Key('splash_ring_painter'),
                          size: const Size(164, 164),
                          painter: SplashRingPainter(
                            ringProgress: _ringProgress.value,
                            detailProgress: _detailReveal.value,
                          ),
                        ),
                        Opacity(
                          key: const Key('splash_logo_opacity'),
                          opacity: _logoOpacity.value,
                          child: Transform.scale(
                            key: const Key('splash_logo_scale'),
                            scale: _logoScale.value,
                            child: const LexivoraMark(size: 108),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Opacity(
                    key: const Key('splash_title_opacity'),
                    opacity: _titleOpacity.value,
                    child: Transform.translate(
                      key: const Key('splash_title_offset'),
                      offset: _titleOffset.value,
                      child: Text(
                        'Articulation',
                        style: textTheme.displayMedium?.copyWith(
                          color: ArticulationSplashColors.primaryText,
                          letterSpacing: -0.6,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Opacity(
                    key: const Key('splash_subtitle_opacity'),
                    opacity: _subtitleOpacity.value,
                    child: Transform.translate(
                      key: const Key('splash_subtitle_offset'),
                      offset: _subtitleOffset.value,
                      child: Text(
                        'English Vocabulary & Speaking Practice',
                        style: textTheme.bodyLarge?.copyWith(
                          color: ArticulationSplashColors.mutedText,
                        ),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Draws the thin forest-green circular stroke around the logo and a subtle
/// champagne-beige open-book / speech arc detail reveal.
class SplashRingPainter extends CustomPainter {
  const SplashRingPainter({
    required this.ringProgress,
    required this.detailProgress,
  });

  final double ringProgress;
  final double detailProgress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final outerRadius = (math.min(size.width, size.height) / 2) - 4;

    if (ringProgress > 0) {
      final ringPaint = Paint()
        ..color = ArticulationSplashColors.forestGreen.withValues(
          alpha: 0.25 + (0.75 * ringProgress),
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round;

      final sweep = 2 * math.pi * ringProgress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: outerRadius),
        -math.pi / 2,
        sweep,
        false,
        ringPaint,
      );
    }

    // Subtle champagne-beige inner arc echoing spoken rhythm & open-book base.
    if (detailProgress > 0) {
      final innerRadius = outerRadius - 9;
      final accentPaint = Paint()
        ..color = ArticulationSplashColors.champagneBeige.withValues(
          alpha: 0.85 * detailProgress,
        )
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..strokeCap = StrokeCap.round;

      // Bottom open-book gentle curve sweep expanding from center outward.
      final bookHalfSweep = (math.pi * 0.26) * detailProgress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerRadius),
        (math.pi / 2) - bookHalfSweep,
        bookHalfSweep * 2,
        false,
        accentPaint,
      );

      // Whisper-subtle speech-wave echo on the upper-right arc.
      final waveSweep = (math.pi * 0.20) * detailProgress;
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: innerRadius),
        -math.pi * 0.14,
        waveSweep,
        false,
        accentPaint..strokeWidth = 1.6,
      );
    }
  }

  @override
  bool shouldRepaint(covariant SplashRingPainter oldDelegate) {
    return oldDelegate.ringProgress != ringProgress ||
        oldDelegate.detailProgress != detailProgress;
  }
}
