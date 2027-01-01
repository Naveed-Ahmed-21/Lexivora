/// Structured 4-week curriculum layered onto the existing 30-day challenge
/// without altering or resetting any learner's completed challenge days.
class JourneyWeek {
  const JourneyWeek({
    required this.weekNumber,
    required this.startDay,
    required this.endDay,
    required this.title,
    required this.focus,
    required this.dailyObjective,
  });

  final int weekNumber;
  final int startDay;
  final int endDay;
  final String title;
  final String focus;
  final String dailyObjective;

  bool containsDay(int dayNumber) =>
      dayNumber >= startDay && dayNumber <= endDay;
}

/// Pure Dart curriculum definitions for Lexivora's 30-day learning journey.
class LearningJourney {
  const LearningJourney._();

  static const List<JourneyWeek> weeks = [
    JourneyWeek(
      weekNumber: 1,
      startDay: 1,
      endDay: 7,
      title: 'Week 1 — Foundations & habit',
      focus: 'Build a steady 10-word daily habit and hear each word aloud.',
      dailyObjective:
          'Learn 10 daily words, listen with TTS, and save 1 quick flashcard '
          'round.',
    ),
    JourneyWeek(
      weekNumber: 2,
      startDay: 8,
      endDay: 14,
      title: 'Week 2 — Recall & sentences',
      focus:
          'Move from recognizing meanings to recalling words inside natural '
          'sentences.',
      dailyObjective:
          'Finish 10 daily words, clear due reviews, and try a quiz or '
          'sentence-completion set.',
    ),
    JourneyWeek(
      weekNumber: 3,
      startDay: 15,
      endDay: 21,
      title: 'Week 3 — Speaking confidence',
      focus:
          'Use new words aloud across everyday situations, meetings, and '
          'interviews.',
      dailyObjective:
          'Complete 10 daily words and practice 1 structured speaking prompt '
          'aloud.',
    ),
    JourneyWeek(
      weekNumber: 4,
      startDay: 22,
      endDay: 30,
      title: 'Week 4 — Consolidation & expression',
      focus:
          'Strengthen overdue and tricky words while practicing independent '
          'speaking.',
      dailyObjective:
          'Learn 10 daily words, revise overdue cards, and try a one-minute '
          'speaking prompt.',
    ),
  ];

  static JourneyWeek weekForDay(int dayNumber) {
    final clamped = dayNumber.clamp(1, 30);
    for (final week in weeks) {
      if (week.containsDay(clamped)) return week;
    }
    return weeks.last;
  }
}
