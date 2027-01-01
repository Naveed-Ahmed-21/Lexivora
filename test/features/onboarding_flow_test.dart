import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/features/onboarding/application/onboarding_controller.dart';
import 'package:lexivora/features/onboarding/domain/onboarding_state.dart';
import 'package:lexivora/shared/providers/app_providers.dart';

import '../fakes/fake_services.dart';

void main() {
  group('OnboardingController', () {
    test(
      'advances, goes back, skips, validates, persists, and resets',
      () async {
        final fakePrefs = FakePreferencesService();
        final container = ProviderContainer(
          overrides: [preferencesServiceProvider.overrideWithValue(fakePrefs)],
        );
        addTearDown(container.dispose);

        final controller = container.read(
          onboardingControllerProvider.notifier,
        );

        expect(container.read(onboardingControllerProvider).currentStep, 0);

        controller.nextStep();
        expect(container.read(onboardingControllerProvider).currentStep, 1);

        controller.previousStep();
        expect(container.read(onboardingControllerProvider).currentStep, 0);

        controller.skipToPersonalization();
        expect(container.read(onboardingControllerProvider).currentStep, 2);

        controller.updateDisplayName('A');
        expect(await controller.completeOnboarding(), isFalse);
        expect(
          container.read(onboardingControllerProvider).nameError,
          isNotNull,
        );
        expect(fakePrefs.hasCompletedOnboarding, isFalse);

        controller.updateDisplayName('  Sam  ');
        controller.selectFocus(LearningFocus.career);
        expect(await controller.completeOnboarding(), isTrue);
        expect(fakePrefs.hasCompletedOnboarding, isTrue);
        expect(fakePrefs.displayName, 'Sam');
        expect(fakePrefs.learningFocusKey, 'career');

        controller.reset();
        expect(container.read(onboardingControllerProvider).currentStep, 0);
        expect(container.read(onboardingControllerProvider).displayName, '');
        expect(
          container.read(onboardingControllerProvider).focus,
          LearningFocus.everyday,
        );
      },
    );
  });

  group('Splash and Onboarding flow', () {
    testWidgets('navigates from splash through onboarding to Today', (
      tester,
    ) async {
      final fakePrefs = FakePreferencesService();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            preferencesServiceProvider.overrideWithValue(fakePrefs),
            ttsServiceProvider.overrideWithValue(FakeTtsService()),
            clockProvider.overrideWithValue(() => DateTime(2026, 12, 27, 9)),
          ],
          child: const LexivoraApp(),
        ),
      );

      expect(find.text('Articulation'), findsOneWidget);
      expect(
        find.text('English Vocabulary & Speaking Practice'),
        findsOneWidget,
      );

      await tester.pump(AppMotion.splashDelay);
      await tester.pumpAndSettle();

      expect(find.text('Ten words a day, built to stick'), findsOneWidget);
      expect(find.text('articulate'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Hear, recall, and speak'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      expect(find.text('Set your starting focus'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField), 'A');
      await tester.tap(find.text('Get started'));
      await tester.pump();
      expect(
        find.text('Enter at least 2 characters, or leave this blank'),
        findsOneWidget,
      );

      await tester.enterText(find.byType(TextFormField), 'Asha');
      await tester.ensureVisible(find.text('Career and interviews'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Career and interviews'));
      await tester.pump();
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();

      expect(fakePrefs.hasCompletedOnboarding, isTrue);
      expect(find.text('Today for Asha'), findsOneWidget);
      expect(find.text('of 10 learned'), findsOneWidget);
    });

    testWidgets('renders without overflow on compact phone with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        MediaQuery(
          data: const MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.3),
            disableAnimations: true,
          ),
          child: ProviderScope(
            overrides: [
              preferencesServiceProvider.overrideWithValue(
                FakePreferencesService(),
              ),
              ttsServiceProvider.overrideWithValue(FakeTtsService()),
            ],
            child: const LexivoraApp(),
          ),
        ),
      );

      await tester.pump(AppMotion.splashDelay);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Skip'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
