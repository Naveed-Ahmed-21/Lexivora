/// Structured speaking practice modes powered by curated offline prompts and
/// device speech-to-text transcription.
///
/// These are **not** interactive AI roleplays and do not score pronunciation,
/// word stress, or phoneme accuracy.
enum StructuredSpeakingMode {
  dailyConversation(
    key: 'daily_conversation',
    label: 'Daily Conversation',
    description: 'Practical everyday scenarios such as introductions, shopping, dining, and travel.',
    audience: 'Everyday learners & travelers',
    estimatedDurationLabel: '20–45s',
  ),
  interviewPractice(
    key: 'interview_practice',
    label: 'Interview Practice',
    description: 'Common interview questions with talking points so you can answer naturally.',
    audience: 'Students & job seekers',
    estimatedDurationLabel: '30–60s',
  ),
  meetingPractice(
    key: 'meeting_practice',
    label: 'Meeting Practice',
    description: 'Workplace scenarios for updates, questions, opinions, and polite disagreement.',
    audience: 'Professionals & teams',
    estimatedDurationLabel: '30–60s',
  ),
  oneMinuteSpeaking(
    key: 'one_minute_speaking',
    label: 'One-Minute Speaking',
    description: 'Timed 60-second topic prompts to build comfort speaking continuously aloud.',
    audience: 'All learners building fluency habits',
    estimatedDurationLabel: '60s target',
    defaultTargetDurationSeconds: 60,
  );

  const StructuredSpeakingMode({
    required this.key,
    required this.label,
    required this.description,
    required this.audience,
    required this.estimatedDurationLabel,
    this.defaultTargetDurationSeconds,
  });

  final String key;
  final String label;
  final String description;
  final String audience;
  final String estimatedDurationLabel;
  final int? defaultTargetDurationSeconds;

  static StructuredSpeakingMode? tryFromKey(String? raw) {
    if (raw == null) return null;
    final normalized = raw.trim().toLowerCase();
    for (final mode in StructuredSpeakingMode.values) {
      if (mode.key == normalized) return mode;
    }
    return null;
  }
}
