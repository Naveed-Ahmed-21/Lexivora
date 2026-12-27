import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/onboarding_state.dart';

/// Riverpod 3 controller for the Task 01 onboarding foundation flow.
///
/// State is kept in memory for this milestone; persistent storage and Firebase
/// account syncing will be added in later tasks.
class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() => const OnboardingState();

  void nextStep() {
    if (state.isLastStep) return;
    state = state.copyWith(currentStep: state.currentStep + 1);
  }

  void previousStep() {
    if (state.isFirstStep) return;
    state = state.copyWith(currentStep: state.currentStep - 1);
  }

  void skipToPersonalization() {
    state = state.copyWith(currentStep: OnboardingState.totalSteps - 1);
  }

  void updateDisplayName(String value) {
    state = state.copyWith(displayName: value, clearNameError: true);
  }

  void selectFocus(LearningFocus focus) {
    state = state.copyWith(focus: focus);
  }

  /// Validates the optional display name before finishing onboarding.
  ///
  /// Blank names are allowed because account setup is deferred to a later task.
  /// If a learner enters a name, it must be at least 2 characters.
  bool validateBeforeComplete() {
    final trimmed = state.displayName.trim();
    if (trimmed.isNotEmpty && trimmed.length < 2) {
      state = state.copyWith(
        nameError: 'Enter at least 2 characters, or leave this blank',
      );
      return false;
    }
    state = state.copyWith(displayName: trimmed, clearNameError: true);
    return true;
  }

  void reset() {
    state = const OnboardingState();
  }
}

final onboardingControllerProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );
