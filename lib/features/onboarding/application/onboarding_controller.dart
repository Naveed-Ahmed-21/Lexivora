import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../shared/providers/app_providers.dart';
import '../domain/onboarding_state.dart';

/// Riverpod 3 controller for Lexivora onboarding with local persistence.
class OnboardingController extends Notifier<OnboardingState> {
  @override
  OnboardingState build() {
    final prefs = ref.watch(preferencesServiceProvider);
    final savedFocus = LearningFocus.values.firstWhere(
      (item) => item.name == prefs.learningFocusKey,
      orElse: () => LearningFocus.everyday,
    );
    return OnboardingState(displayName: prefs.displayName, focus: savedFocus);
  }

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

  /// Validates and persists onboarding completion and learner preferences.
  Future<bool> completeOnboarding() async {
    if (!validateBeforeComplete()) return false;
    final prefs = ref.read(preferencesServiceProvider);
    await prefs.saveOnboarding(
      displayName: state.displayName,
      learningFocusKey: state.focus.name,
    );
    return true;
  }

  /// Persists an updated display name from Profile while keeping onboarding
  /// completion and learning focus intact. Returns an error message when
  /// invalid, or `null` on success.
  Future<String?> updateProfileDisplayName(String rawName) async {
    final trimmed = rawName.trim();
    if (trimmed.isNotEmpty && trimmed.length < 2) {
      return 'Enter at least 2 characters, or leave blank.';
    }
    if (trimmed.length > 60) {
      return 'Display name must be 60 characters or fewer.';
    }

    final prefs = ref.read(preferencesServiceProvider);
    await prefs.saveOnboarding(
      displayName: trimmed,
      learningFocusKey: state.focus.name,
    );
    state = state.copyWith(displayName: trimmed, clearNameError: true);
    return null;
  }

  void reset() {
    state = const OnboardingState();
  }
}

final onboardingControllerProvider =
    NotifierProvider<OnboardingController, OnboardingState>(
      OnboardingController.new,
    );

/// Whether the learner has already completed onboarding on this device.
final hasCompletedOnboardingProvider = Provider<bool>((ref) {
  return ref.watch(preferencesServiceProvider).hasCompletedOnboarding;
});
