import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/features/splash/presentation/splash_screen.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../fakes/fake_services.dart';

void main() {
  testWidgets(
    'Splash animates logo opacity/scale, ring stroke, detail reveal, and sequential text before routing',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(hasCompletedOnboarding: true),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
          ],
          child: const LexivoraApp(),
        ),
      );

      // Frame 0: Warm Ivory background immediate; elements start hidden/scaled.
      final scaffold = tester.widget<Scaffold>(find.byType(Scaffold).first);
      expect(scaffold.backgroundColor, ArticulationSplashColors.warmIvory);
      expect(
        AppMotion.splashDelay.inMilliseconds,
        inInclusiveRange(1200, 1600),
      );

      double readOpacity(String key) =>
          tester.widget<Opacity>(find.byKey(Key(key))).opacity;
      double readScale(String key) =>
          tester.widget<Transform>(find.byKey(Key(key))).transform.entry(0, 0);
      double readTranslateY(String key) =>
          tester.widget<Transform>(find.byKey(Key(key))).transform.entry(1, 3);
      SplashRingPainter readPainter() =>
          tester
                  .widget<CustomPaint>(
                    find.byKey(const Key('splash_ring_painter')),
                  )
                  .painter!
              as SplashRingPainter;

      expect(readOpacity('splash_logo_opacity'), equals(0.0));
      expect(readScale('splash_logo_scale'), closeTo(0.85, 0.001));
      expect(readPainter().ringProgress, equals(0.0));
      expect(readPainter().detailProgress, equals(0.0));
      expect(readOpacity('splash_title_opacity'), equals(0.0));
      expect(readOpacity('splash_subtitle_opacity'), equals(0.0));

      // Kick post-frame animation start, then advance to ~350 ms (logo mid-reveal).
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));

      final logoOpacityEarly = readOpacity('splash_logo_opacity');
      final logoScaleEarly = readScale('splash_logo_scale');
      final ringEarly = readPainter().ringProgress;
      expect(logoOpacityEarly, greaterThan(0.2));
      expect(logoOpacityEarly, lessThan(1.0));
      expect(logoScaleEarly, greaterThan(0.85));
      expect(logoScaleEarly, lessThan(1.0));
      expect(ringEarly, greaterThan(0.0));
      expect(ringEarly, lessThan(1.0));
      // Subtitle has not started yet while logo & ring draw.
      expect(readOpacity('splash_subtitle_opacity'), equals(0.0));

      // Advance to ~800 ms: logo done, ring & detail progressing, title visible & gliding, subtitle emerging.
      await tester.pump(const Duration(milliseconds: 450));
      expect(readOpacity('splash_logo_opacity'), closeTo(1.0, 0.01));
      expect(readScale('splash_logo_scale'), closeTo(1.0, 0.01));
      expect(readPainter().ringProgress, greaterThan(ringEarly));
      expect(readPainter().detailProgress, greaterThan(0.0));
      expect(readOpacity('splash_title_opacity'), greaterThan(0.2));
      expect(readTranslateY('splash_title_offset'), lessThan(14.0));
      expect(readTranslateY('splash_title_offset'), greaterThanOrEqualTo(0.0));
      expect(find.bySemanticsLabel('Articulation logo'), findsOneWidget);

      // Advance to ~1150 ms: subtitle visibly animating in after title.
      await tester.pump(const Duration(milliseconds: 350));
      expect(readOpacity('splash_subtitle_opacity'), greaterThan(0.2));
      expect(readPainter().ringProgress, closeTo(1.0, 0.001));
      expect(readPainter().detailProgress, closeTo(1.0, 0.001));
      expect(find.byType(SplashScreen), findsOneWidget);

      // Finish animation -> immediately transitions to Today.
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.byType(SplashScreen), findsNothing);
      expect(find.text('Today'), findsWidgets);
    },
  );

  testWidgets('Splash respects reduced motion and routes cleanly', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesServiceProvider.overrideWithValue(
            FakePreferencesService(hasCompletedOnboarding: true),
          ),
          ttsServiceProvider.overrideWithValue(FakeTtsService()),
        ],
        child: const MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: LexivoraApp(),
        ),
      ),
    );

    double readOpacity(String key) =>
        tester.widget<Opacity>(find.byKey(Key(key))).opacity;
    double readScale(String key) =>
        tester.widget<Transform>(find.byKey(Key(key))).transform.entry(0, 0);
    SplashRingPainter readPainter() =>
        tester
                .widget<CustomPaint>(
                  find.byKey(const Key('splash_ring_painter')),
                )
                .painter!
            as SplashRingPainter;

    // Immediately fully visible with zero transform offset.
    expect(readOpacity('splash_logo_opacity'), equals(1.0));
    expect(readScale('splash_logo_scale'), equals(1.0));
    expect(readPainter().ringProgress, equals(1.0));
    expect(readPainter().detailProgress, equals(1.0));
    expect(readOpacity('splash_title_opacity'), equals(1.0));
    expect(readOpacity('splash_subtitle_opacity'), equals(1.0));

    await tester.pump(const Duration(milliseconds: 150));
    await tester.pumpAndSettle();
    expect(find.byType(SplashScreen), findsNothing);
    expect(find.text('Today'), findsWidgets);
  });

  testWidgets(
    'Splash disposes controller safely when unmounted mid-animation',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(
              FakePreferencesService(),
            ),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
          ],
          child: const LexivoraApp(),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      // Unmount mid-animation and ensure no ticker/disposal exception fires.
      await tester.pumpWidget(const SizedBox.shrink());
      expect(tester.takeException(), isNull);
    },
  );
}
