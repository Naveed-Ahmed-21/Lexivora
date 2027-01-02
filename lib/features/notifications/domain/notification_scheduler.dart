import 'notification_models.dart';

/// Pure Dart, timezone- and DST-safe notification scheduling engine.
///
/// Produces at most one [PlannedNotification] per [NotificationCategory] using
/// stable IDs (`1001`–`1006`) so duplicates are impossible and completed goals
/// never generate noisy reminders.
class NotificationScheduler {
  const NotificationScheduler._();

  static const Duration _minLeadTime = Duration(seconds: 15);

  /// Computes the desired set of upcoming local notifications for the given
  /// [preferences], real [context], [permissionState], and local [now].
  static List<PlannedNotification> buildSchedule({
    required NotificationPreferences preferences,
    required NotificationContextSnapshot context,
    required NotificationPermissionState permissionState,
    required DateTime now,
  }) {
    if (!preferences.masterEnabled || !permissionState.isGranted) {
      return const [];
    }

    final localNow = now.toLocal();
    final plans = <PlannedNotification>[];

    // 1. Daily vocabulary reminder (repeats daily; shifts to tomorrow when done).
    if (preferences.dailyVocabEnabled) {
      final scheduledAt = _nextScheduledLocalTime(
        time: preferences.dailyVocabTime,
        now: localNow,
        quietHours: preferences.quietHours,
        skipToday: context.dailyVocabCompletedToday,
      );
      final remaining =
          context.dailyVocabTarget - context.dailyVocabCompletedCount;
      final body =
          (!context.dailyVocabCompletedToday &&
              context.dailyVocabCompletedCount > 0 &&
              remaining > 0)
          ? remaining == 1
                ? '1 word left to reach your daily ${context.dailyVocabTarget}-word goal.'
                : '$remaining words left to reach your daily ${context.dailyVocabTarget}-word goal.'
          : 'Complete your daily ${context.dailyVocabTarget}-word vocabulary session.';

      plans.add(
        PlannedNotification(
          category: NotificationCategory.dailyVocabulary,
          scheduledAt: scheduledAt,
          title: 'Time for today’s ${context.dailyVocabTarget} words',
          body: body,
          payloadRoute: NotificationCategory.dailyVocabulary.route,
          repeatsDaily: true,
        ),
      );
    }

    // 2. SM-2 spaced-repetition review reminder (one-shot based on real due queue).
    if (preferences.reviewEnabled) {
      final reviewPlan = _planReviewNotification(
        preferences: preferences,
        context: context,
        now: localNow,
      );
      if (reviewPlan != null) {
        plans.add(reviewPlan);
      }
    }

    // 3. Speaking practice reminder (repeats daily; shifts to tomorrow when done).
    if (preferences.speakingEnabled) {
      final scheduledAt = _nextScheduledLocalTime(
        time: preferences.speakingTime,
        now: localNow,
        quietHours: preferences.quietHours,
        skipToday: context.speakingCompletedToday,
      );
      plans.add(
        PlannedNotification(
          category: NotificationCategory.speakingPractice,
          scheduledAt: scheduledAt,
          title: 'Practice speaking aloud',
          body: 'Take two minutes to practice a word or sentence aloud.',
          payloadRoute: NotificationCategory.speakingPractice.route,
          repeatsDaily: true,
        ),
      );
    }

    // 4. Learning streak reminder (repeats daily; shifts to tomorrow once qualified).
    if (preferences.streakEnabled) {
      final scheduledAt = _nextScheduledLocalTime(
        time: preferences.streakTime,
        now: localNow,
        quietHours: preferences.quietHours,
        skipToday: context.dailyLearningActivityCompletedToday,
      );
      final title = context.currentStreak > 0
          ? 'Keep your ${context.currentStreak}-day streak going'
          : 'Keep your daily learning habit alive';
      plans.add(
        PlannedNotification(
          category: NotificationCategory.streakReminder,
          scheduledAt: scheduledAt,
          title: title,
          body: 'Finish today’s vocabulary goal before the day ends.',
          payloadRoute: NotificationCategory.streakReminder.route,
          repeatsDaily: true,
        ),
      );
    }

    // 5. Weekly challenge reminder (one-shot; omitted when complete).
    if (preferences.weeklyChallengeEnabled) {
      final weeklyPlan = _planWeeklyChallengeNotification(
        preferences: preferences,
        context: context,
        now: localNow,
      );
      if (weeklyPlan != null) {
        plans.add(weeklyPlan);
      }
    }

    // 6. 30-day challenge reminder (one-shot; omitted when complete).
    if (preferences.thirtyDayChallengeEnabled) {
      final thirtyDayPlan = _planThirtyDayChallengeNotification(
        preferences: preferences,
        context: context,
        now: localNow,
      );
      if (thirtyDayPlan != null) {
        plans.add(thirtyDayPlan);
      }
    }

    return List<PlannedNotification>.unmodifiable(plans);
  }

  static PlannedNotification? _planReviewNotification({
    required NotificationPreferences preferences,
    required NotificationContextSnapshot context,
    required DateTime now,
  }) {
    if (context.dueReviewCount > 0) {
      final scheduledAt = _nextScheduledLocalTime(
        time: preferences.reviewTime,
        now: now,
        quietHours: preferences.quietHours,
        skipToday: false,
      );
      final label = context.dueReviewCount == 1
          ? '1 word is ready for review'
          : '${context.dueReviewCount} words are ready for review';
      return PlannedNotification(
        category: NotificationCategory.reviewDue,
        scheduledAt: scheduledAt,
        title: label,
        body: 'Quickly review due cards to strengthen long-term recall.',
        payloadRoute: NotificationCategory.reviewDue.route,
      );
    }

    final nextDue = context.nextScheduledReviewAt?.toLocal();
    if (nextDue == null) return null;

    var candidate = DateTime(
      nextDue.year,
      nextDue.month,
      nextDue.day,
      preferences.reviewTime.hour,
      preferences.reviewTime.minute,
    );
    if (candidate.isBefore(nextDue)) {
      candidate = nextDue;
    }
    candidate = preferences.quietHours.adjustOutOfQuietHours(candidate);
    if (!candidate.isAfter(now.add(_minLeadTime))) {
      candidate = _nextScheduledLocalTime(
        time: preferences.reviewTime,
        now: now,
        quietHours: preferences.quietHours,
        skipToday: false,
      );
    }

    return PlannedNotification(
      category: NotificationCategory.reviewDue,
      scheduledAt: candidate,
      title: 'Vocabulary reviews are due',
      body: 'Your next spaced-repetition flashcard review is ready.',
      payloadRoute: NotificationCategory.reviewDue.route,
    );
  }

  static PlannedNotification? _planWeeklyChallengeNotification({
    required NotificationPreferences preferences,
    required NotificationContextSnapshot context,
    required DateTime now,
  }) {
    if (context.weeklyChallengeComplete || context.weeklyChallengeTarget <= 0) {
      return null;
    }
    final remaining =
        (context.weeklyChallengeTarget - context.weeklyChallengeCurrent).clamp(
          0,
          context.weeklyChallengeTarget,
        );
    if (remaining <= 0) return null;

    final scheduledAt = _nextScheduledLocalTime(
      time: preferences.weeklyChallengeTime,
      now: now,
      quietHours: preferences.quietHours,
      skipToday: false,
    );
    final body = remaining == 1
        ? '1 step left for this week’s goal.'
        : '$remaining steps left for this week’s goal.';
    final rawTitle = context.weeklyChallengeTitle?.trim() ?? '';
    final title = rawTitle.isNotEmpty ? rawTitle : 'Weekly challenge progress';

    return PlannedNotification(
      category: NotificationCategory.weeklyChallenge,
      scheduledAt: scheduledAt,
      title: title,
      body: body,
      payloadRoute: NotificationCategory.weeklyChallenge.route,
    );
  }

  static PlannedNotification? _planThirtyDayChallengeNotification({
    required NotificationPreferences preferences,
    required NotificationContextSnapshot context,
    required DateTime now,
  }) {
    if (context.thirtyDayComplete || context.thirtyDayTarget <= 0) {
      return null;
    }
    final remaining =
        (context.thirtyDayTarget - context.thirtyDayCompletedCount).clamp(
          0,
          context.thirtyDayTarget,
        );
    if (remaining <= 0) return null;

    final scheduledAt = _nextScheduledLocalTime(
      time: preferences.thirtyDayChallengeTime,
      now: now,
      quietHours: preferences.quietHours,
      skipToday: context.thirtyDayCompletedToday,
    );
    final nextDay = (context.thirtyDayCompletedCount + 1).clamp(
      1,
      context.thirtyDayTarget,
    );
    final remainingLabel = remaining == 1
        ? '1 day remaining.'
        : '$remaining days remaining.';

    return PlannedNotification(
      category: NotificationCategory.thirtyDayChallenge,
      scheduledAt: scheduledAt,
      title: '30-day challenge: Day $nextDay',
      body:
          '${context.thirtyDayCompletedCount} of ${context.thirtyDayTarget} days complete. $remainingLabel',
      payloadRoute: NotificationCategory.thirtyDayChallenge.route,
    );
  }

  /// Resolves the next local calendar [DateTime] matching wall-clock [time]
  /// (DST-safe via local calendar construction) that is outside [quietHours]
  /// and strictly in the future relative to [now].
  static DateTime _nextScheduledLocalTime({
    required NotificationTimeOfDay time,
    required DateTime now,
    required QuietHours quietHours,
    required bool skipToday,
  }) {
    final startOffset = skipToday ? 1 : 0;
    for (var offset = startOffset; offset <= 3; offset++) {
      final raw = DateTime(
        now.year,
        now.month,
        now.day + offset,
        time.hour,
        time.minute,
      );
      final adjusted = quietHours.adjustOutOfQuietHours(raw);
      if (adjusted.isAfter(now.add(_minLeadTime))) {
        return adjusted;
      }
    }
    return DateTime(now.year, now.month, now.day + 1, time.hour, time.minute);
  }
}
