import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lexivora/app/app.dart';
import 'package:lexivora/app/theme/app_spacing.dart';
import 'package:lexivora/features/onboarding/application/onboarding_controller.dart';
import 'package:lexivora/features/onboarding/domain/onboarding_state.dart';

void main() {
  group('OnboardingController', () {
    test('advances, goes back, skips, validates, and resets cleanly', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final controller = container.read(onboardingControllerProvider.notifier);

      expect(container.read(onboardingControllerProvider).currentStep, 0);

      controller.nextStep();
      expect(container.read(onboardingControllerProvider).currentStep, 1);

      controller.previousStep();
      expect(container.read(onboardingControllerProvider).currentStep, 0);

      controller.skipToPersonalization();
      expect(container.read(onboardingControllerProvider).currentStep, 2);

      controller.updateDisplayName('A');
      expect(controller.validateBeforeComplete(), isFalse);
      expect(container.read(onboardingControllerProvider).nameError, isNotNull);

      controller.updateDisplayName('  Sam  ');
      controller.selectFocus(LearningFocus.career);
      expect(controller.validateBeforeComplete(), isTrue);
      expect(container.read(onboardingControllerProvider).displayName, 'Sam');
      expect(
        container.read(onboardingControllerProvider).focus,
        LearningFocus.career,
      );

      controller.reset();
      expect(container.read(onboardingControllerProvider).currentStep, 0);
      expect(container.read(onboardingControllerProvider).displayName, '');
      expect(
        container.read(onboardingControllerProvider).focus,
        LearningFocus.everyday,
      );
    });
  });

  group('Splash and Onboarding flow', () {
    testWidgets(
      'navigates from splash through onboarding to foundation ready',
      (tester) async {
        await tester.pumpWidget(const ProviderScope(child: LexivoraApp()));

        expect(find.text('Lexivora'), findsOneWidget);
        expect(find.text('Learn words. Find your voice.'), findsOneWidget);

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

        expect(find.text('Ready, Asha'), findsOneWidget);
        expect(find.text('Career and interviews'), findsOneWidget);
        expect(find.text('10 words per day'), findsOneWidget);
      },
    );

    testWidgets('renders without overflow on compact phone with large text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(
        const MediaQuery(
          data: MediaQueryData(
            size: Size(360, 640),
            textScaler: TextScaler.linear(1.3),
            disableAnimations: true,
          ),
          child: ProviderScope(child: LexivoraApp()),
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
