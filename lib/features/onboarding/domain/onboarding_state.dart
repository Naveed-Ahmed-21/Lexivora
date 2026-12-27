/// Focus options a learner can select during onboarding.
enum LearningFocus {
  everyday(
    label: 'Everyday clarity',
    description: 'Build clear, natural vocabulary for daily conversations',
  ),
  career(
    label: 'Career and interviews',
    description: 'Communicate ideas concisely at work and in interviews',
  ),
  academic(
    label: 'Academic writing',
    description: 'Strengthen reading comprehension and structured expression',
  );

  const LearningFocus({required this.label, required this.description});

  final String label;
  final String description;
}

/// Immutable draft state captured across the onboarding foundation flow.
class OnboardingState {
  const OnboardingState({
    this.currentStep = 0,
    this.displayName = '',
    this.focus = LearningFocus.everyday,
    this.nameError,
  });

  static const int totalSteps = 3;

  final int currentStep;
  final String displayName;
  final LearningFocus focus;
  final String? nameError;

  bool get isFirstStep => currentStep == 0;
  bool get isLastStep => currentStep >= totalSteps - 1;
  double get progress => (currentStep + 1) / totalSteps;

  OnboardingState copyWith({
    int? currentStep,
    String? displayName,
    LearningFocus? focus,
    String? nameError,
    bool clearNameError = false,
  }) {
    return OnboardingState(
      currentStep: currentStep ?? this.currentStep,
      displayName: displayName ?? this.displayName,
      focus: focus ?? this.focus,
      nameError: clearNameError ? null : (nameError ?? this.nameError),
    );
  }
}
