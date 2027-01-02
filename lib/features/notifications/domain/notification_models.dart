import 'dart:convert';

import '../../../app/router.dart';

/// Supported local reminder categories in Articulation.
enum NotificationCategory {
  dailyVocabulary(
    id: 1001,
    channelId: 'articulation_daily_vocab',
    channelName: 'Daily vocabulary',
    channelDescription: 'Daily reminders to complete your 10-word session.',
    iosCategoryId: 'daily_vocab',
    route: AppRoutes.today,
    label: 'Daily vocabulary reminder',
  ),
  reviewDue(
    id: 1002,
    channelId: 'articulation_review',
    channelName: 'Spaced-repetition reviews',
    channelDescription: 'Reminders when vocabulary reviews become due.',
    iosCategoryId: 'review_due',
    route: AppRoutes.flashcards,
    label: 'Review reminder',
  ),
  speakingPractice(
    id: 1003,
    channelId: 'articulation_speaking',
    channelName: 'Speaking practice',
    channelDescription: 'Optional reminders for speaking aloud.',
    iosCategoryId: 'speaking_practice',
    route: AppRoutes.speaking,
    label: 'Speaking reminder',
  ),
  streakReminder(
    id: 1004,
    channelId: 'articulation_streak',
    channelName: 'Streak reminders',
    channelDescription: 'Evening reminders before the day ends.',
    iosCategoryId: 'streak_reminder',
    route: AppRoutes.today,
    label: 'Streak reminder',
  ),
  weeklyChallenge(
    id: 1005,
    channelId: 'articulation_challenge',
    channelName: 'Weekly challenge',
    channelDescription: 'Reminders for incomplete weekly learning goals.',
    iosCategoryId: 'weekly_challenge',
    route: AppRoutes.progress,
    label: 'Weekly challenge reminder',
  ),
  thirtyDayChallenge(
    id: 1006,
    channelId: 'articulation_thirty_day_challenge',
    channelName: '30-day challenge',
    channelDescription: 'Reminders for your 30-day vocabulary challenge.',
    iosCategoryId: 'thirty_day_challenge',
    route: AppRoutes.challenge,
    label: '30-day challenge reminder',
  );

  const NotificationCategory({
    required this.id,
    required this.channelId,
    required this.channelName,
    required this.channelDescription,
    required this.iosCategoryId,
    required this.route,
    required this.label,
  });

  final int id;
  final String channelId;
  final String channelName;
  final String channelDescription;
  final String iosCategoryId;
  final String route;
  final String label;

  static NotificationCategory? fromRoute(String? route) {
    if (route == null || route.trim().isEmpty) return null;
    for (final category in NotificationCategory.values) {
      if (category.route == route.trim()) return category;
    }
    return null;
  }

  static NotificationCategory fromChannelOrDefault(String? channelId) {
    if (channelId == null || channelId.trim().isEmpty) {
      return NotificationCategory.dailyVocabulary;
    }
    for (final category in NotificationCategory.values) {
      if (category.channelId == channelId.trim()) return category;
    }
    return NotificationCategory.dailyVocabulary;
  }

  /// Resolves an untrusted notification payload string into an allowed in-app
  /// route, rejecting external or unknown routes.
  static String? safeRouteFromPayload(String? payload) {
    if (payload == null) return null;
    final trimmed = payload.trim();
    if (trimmed.isEmpty) return null;
    const allowedRoutes = {
      AppRoutes.today,
      AppRoutes.flashcards,
      AppRoutes.speaking,
      AppRoutes.challenge,
      AppRoutes.progress,
      AppRoutes.notifications,
    };
    if (allowedRoutes.contains(trimmed)) return trimmed;
    return null;
  }
}

/// All stable IDs managed by the local notification scheduler.
final List<int> kManagedNotificationIds = List<int>.unmodifiable(
  NotificationCategory.values.map((c) => c.id),
);

/// Current OS notification authorization state.
enum NotificationPermissionState {
  unknown,
  notDetermined,
  granted,
  denied,
  permanentlyDenied,
  unavailable;

  bool get isGranted => this == NotificationPermissionState.granted;

  bool get isDeniedOrBlocked =>
      this == NotificationPermissionState.denied ||
      this == NotificationPermissionState.permanentlyDenied;

  String get label => switch (this) {
    NotificationPermissionState.granted => 'Allowed',
    NotificationPermissionState.notDetermined => 'Not requested yet',
    NotificationPermissionState.denied => 'Denied',
    NotificationPermissionState.permanentlyDenied =>
      'Blocked in system settings',
    NotificationPermissionState.unavailable => 'Unavailable on this device',
    NotificationPermissionState.unknown => 'Checking…',
  };
}

/// Simple immutable wall-clock hour/minute value without Flutter UI dependency.
class NotificationTimeOfDay {
  const NotificationTimeOfDay({required this.hour, required this.minute})
    : assert(hour >= 0 && hour <= 23),
      assert(minute >= 0 && minute <= 59);

  final int hour;
  final int minute;

  int get minutesSinceMidnight => hour * 60 + minute;

  String format24h() {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String format12h() {
    final period = hour >= 12 ? 'PM' : 'AM';
    final hour12 = hour % 12 == 0 ? 12 : hour % 12;
    final m = minute.toString().padLeft(2, '0');
    return '$hour12:$m $period';
  }

  Map<String, Object> toMap() => {'hour': hour, 'minute': minute};

  static NotificationTimeOfDay tryFromMap(
    Object? raw, {
    required NotificationTimeOfDay fallback,
  }) {
    if (raw is! Map) return fallback;
    final hour = raw['hour'];
    final minute = raw['minute'];
    if (hour is! int || minute is! int) return fallback;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return fallback;
    return NotificationTimeOfDay(hour: hour, minute: minute);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationTimeOfDay &&
          hour == other.hour &&
          minute == other.minute;

  @override
  int get hashCode => Object.hash(hour, minute);
}

/// Quiet-hours window during which reminders must not fire.
class QuietHours {
  const QuietHours({
    this.enabled = true,
    this.start = const NotificationTimeOfDay(hour: 22, minute: 0),
    this.end = const NotificationTimeOfDay(hour: 7, minute: 30),
  });

  final bool enabled;
  final NotificationTimeOfDay start;
  final NotificationTimeOfDay end;

  /// Whether [time] lies inside the quiet-hours interval.
  /// Handles both overnight windows (e.g. `22:00 → 07:30`) and same-day
  /// windows (e.g. `13:00 → 15:00`).
  bool contains(NotificationTimeOfDay time) {
    if (!enabled || start == end) return false;
    final t = time.minutesSinceMidnight;
    final s = start.minutesSinceMidnight;
    final e = end.minutesSinceMidnight;
    if (s < e) {
      return t >= s && t < e;
    }
    return t >= s || t < e;
  }

  /// Shifts [candidate] to the end of quiet hours if it falls inside them.
  DateTime adjustOutOfQuietHours(DateTime candidate) {
    final tod = NotificationTimeOfDay(
      hour: candidate.hour,
      minute: candidate.minute,
    );
    if (!contains(tod)) return candidate;

    final s = start.minutesSinceMidnight;
    final e = end.minutesSinceMidnight;
    final t = tod.minutesSinceMidnight;
    var dayOffset = 0;
    if (s > e && t >= s) {
      dayOffset = 1;
    }
    return DateTime(
      candidate.year,
      candidate.month,
      candidate.day + dayOffset,
      end.hour,
      end.minute,
    );
  }

  QuietHours copyWith({
    bool? enabled,
    NotificationTimeOfDay? start,
    NotificationTimeOfDay? end,
  }) {
    return QuietHours(
      enabled: enabled ?? this.enabled,
      start: start ?? this.start,
      end: end ?? this.end,
    );
  }

  Map<String, Object> toMap() => {
    'enabled': enabled,
    'start': start.toMap(),
    'end': end.toMap(),
  };

  static QuietHours tryFromMap(Object? raw) {
    if (raw is! Map) return const QuietHours();
    return QuietHours(
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : true,
      start: NotificationTimeOfDay.tryFromMap(
        raw['start'],
        fallback: const NotificationTimeOfDay(hour: 22, minute: 0),
      ),
      end: NotificationTimeOfDay.tryFromMap(
        raw['end'],
        fallback: const NotificationTimeOfDay(hour: 7, minute: 30),
      ),
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is QuietHours &&
          enabled == other.enabled &&
          start == other.start &&
          end == other.end;

  @override
  int get hashCode => Object.hash(enabled, start, end);
}

/// Persisted user notification preferences covering all 6 reminder types.
///
/// Defaults keep notifications opt-in at the master switch (`masterEnabled =
/// false`) so the app never prompts unexpectedly on first launch, while
/// pre-selecting non-spammy defaults: daily vocabulary, due SM-2 reviews, and
/// evening streak reminders.
class NotificationPreferences {
  const NotificationPreferences({
    this.masterEnabled = false,
    this.dailyVocabEnabled = true,
    this.dailyVocabTime = const NotificationTimeOfDay(hour: 9, minute: 0),
    this.reviewEnabled = true,
    this.reviewTime = const NotificationTimeOfDay(hour: 14, minute: 0),
    this.speakingEnabled = false,
    this.speakingTime = const NotificationTimeOfDay(hour: 18, minute: 30),
    this.streakEnabled = true,
    this.streakTime = const NotificationTimeOfDay(hour: 20, minute: 30),
    this.weeklyChallengeEnabled = false,
    this.weeklyChallengeTime = const NotificationTimeOfDay(hour: 11, minute: 0),
    this.thirtyDayChallengeEnabled = false,
    this.thirtyDayChallengeTime = const NotificationTimeOfDay(
      hour: 17,
      minute: 30,
    ),
    this.quietHours = const QuietHours(),
    this.hasAskedPermission = false,
    this.hasShownFirstLaunchPrompt = false,
  });

  static const NotificationPreferences defaults = NotificationPreferences();

  final bool masterEnabled;
  final bool dailyVocabEnabled;
  final NotificationTimeOfDay dailyVocabTime;
  final bool reviewEnabled;
  final NotificationTimeOfDay reviewTime;
  final bool speakingEnabled;
  final NotificationTimeOfDay speakingTime;
  final bool streakEnabled;
  final NotificationTimeOfDay streakTime;
  final bool weeklyChallengeEnabled;
  final NotificationTimeOfDay weeklyChallengeTime;
  final bool thirtyDayChallengeEnabled;
  final NotificationTimeOfDay thirtyDayChallengeTime;
  final QuietHours quietHours;
  final bool hasAskedPermission;
  final bool hasShownFirstLaunchPrompt;

  NotificationPreferences copyWith({
    bool? masterEnabled,
    bool? dailyVocabEnabled,
    NotificationTimeOfDay? dailyVocabTime,
    bool? reviewEnabled,
    NotificationTimeOfDay? reviewTime,
    bool? speakingEnabled,
    NotificationTimeOfDay? speakingTime,
    bool? streakEnabled,
    NotificationTimeOfDay? streakTime,
    bool? weeklyChallengeEnabled,
    NotificationTimeOfDay? weeklyChallengeTime,
    bool? thirtyDayChallengeEnabled,
    NotificationTimeOfDay? thirtyDayChallengeTime,
    QuietHours? quietHours,
    bool? hasAskedPermission,
    bool? hasShownFirstLaunchPrompt,
  }) {
    return NotificationPreferences(
      masterEnabled: masterEnabled ?? this.masterEnabled,
      dailyVocabEnabled: dailyVocabEnabled ?? this.dailyVocabEnabled,
      dailyVocabTime: dailyVocabTime ?? this.dailyVocabTime,
      reviewEnabled: reviewEnabled ?? this.reviewEnabled,
      reviewTime: reviewTime ?? this.reviewTime,
      speakingEnabled: speakingEnabled ?? this.speakingEnabled,
      speakingTime: speakingTime ?? this.speakingTime,
      streakEnabled: streakEnabled ?? this.streakEnabled,
      streakTime: streakTime ?? this.streakTime,
      weeklyChallengeEnabled:
          weeklyChallengeEnabled ?? this.weeklyChallengeEnabled,
      weeklyChallengeTime: weeklyChallengeTime ?? this.weeklyChallengeTime,
      thirtyDayChallengeEnabled:
          thirtyDayChallengeEnabled ?? this.thirtyDayChallengeEnabled,
      thirtyDayChallengeTime:
          thirtyDayChallengeTime ?? this.thirtyDayChallengeTime,
      quietHours: quietHours ?? this.quietHours,
      hasAskedPermission: hasAskedPermission ?? this.hasAskedPermission,
      hasShownFirstLaunchPrompt:
          hasShownFirstLaunchPrompt ?? this.hasShownFirstLaunchPrompt,
    );
  }

  Map<String, Object> toMap() => {
    'masterEnabled': masterEnabled,
    'dailyVocabEnabled': dailyVocabEnabled,
    'dailyVocabTime': dailyVocabTime.toMap(),
    'reviewEnabled': reviewEnabled,
    'reviewTime': reviewTime.toMap(),
    'speakingEnabled': speakingEnabled,
    'speakingTime': speakingTime.toMap(),
    'streakEnabled': streakEnabled,
    'streakTime': streakTime.toMap(),
    'weeklyChallengeEnabled': weeklyChallengeEnabled,
    'weeklyChallengeTime': weeklyChallengeTime.toMap(),
    'thirtyDayChallengeEnabled': thirtyDayChallengeEnabled,
    'thirtyDayChallengeTime': thirtyDayChallengeTime.toMap(),
    'quietHours': quietHours.toMap(),
    'hasAskedPermission': hasAskedPermission,
    'hasShownFirstLaunchPrompt': hasShownFirstLaunchPrompt,
  };

  String toJson() => jsonEncode(toMap());

  static NotificationPreferences tryFromJson(String? rawJson) {
    if (rawJson == null || rawJson.trim().isEmpty) return defaults;
    try {
      final decoded = jsonDecode(rawJson);
      if (decoded is! Map) return defaults;
      return NotificationPreferences(
        masterEnabled: decoded['masterEnabled'] is bool
            ? decoded['masterEnabled'] as bool
            : false,
        dailyVocabEnabled: decoded['dailyVocabEnabled'] is bool
            ? decoded['dailyVocabEnabled'] as bool
            : true,
        dailyVocabTime: NotificationTimeOfDay.tryFromMap(
          decoded['dailyVocabTime'],
          fallback: defaults.dailyVocabTime,
        ),
        reviewEnabled: decoded['reviewEnabled'] is bool
            ? decoded['reviewEnabled'] as bool
            : true,
        reviewTime: NotificationTimeOfDay.tryFromMap(
          decoded['reviewTime'],
          fallback: defaults.reviewTime,
        ),
        speakingEnabled: decoded['speakingEnabled'] is bool
            ? decoded['speakingEnabled'] as bool
            : false,
        speakingTime: NotificationTimeOfDay.tryFromMap(
          decoded['speakingTime'],
          fallback: defaults.speakingTime,
        ),
        streakEnabled: decoded['streakEnabled'] is bool
            ? decoded['streakEnabled'] as bool
            : true,
        streakTime: NotificationTimeOfDay.tryFromMap(
          decoded['streakTime'],
          fallback: defaults.streakTime,
        ),
        weeklyChallengeEnabled: decoded['weeklyChallengeEnabled'] is bool
            ? decoded['weeklyChallengeEnabled'] as bool
            : false,
        weeklyChallengeTime: NotificationTimeOfDay.tryFromMap(
          decoded['weeklyChallengeTime'],
          fallback: defaults.weeklyChallengeTime,
        ),
        thirtyDayChallengeEnabled: decoded['thirtyDayChallengeEnabled'] is bool
            ? decoded['thirtyDayChallengeEnabled'] as bool
            : false,
        thirtyDayChallengeTime: NotificationTimeOfDay.tryFromMap(
          decoded['thirtyDayChallengeTime'],
          fallback: defaults.thirtyDayChallengeTime,
        ),
        quietHours: QuietHours.tryFromMap(decoded['quietHours']),
        hasAskedPermission: decoded['hasAskedPermission'] is bool
            ? decoded['hasAskedPermission'] as bool
            : false,
        // Safe upgrade migration: any pre-Task-27 saved preferences record
        // (whether reminders were enabled or explicitly disabled) counts as
        // already onboarded so existing users are never re-prompted.
        hasShownFirstLaunchPrompt: decoded['hasShownFirstLaunchPrompt'] is bool
            ? decoded['hasShownFirstLaunchPrompt'] as bool
            : true,
      );
    } on FormatException {
      return defaults;
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationPreferences &&
          masterEnabled == other.masterEnabled &&
          dailyVocabEnabled == other.dailyVocabEnabled &&
          dailyVocabTime == other.dailyVocabTime &&
          reviewEnabled == other.reviewEnabled &&
          reviewTime == other.reviewTime &&
          speakingEnabled == other.speakingEnabled &&
          speakingTime == other.speakingTime &&
          streakEnabled == other.streakEnabled &&
          streakTime == other.streakTime &&
          weeklyChallengeEnabled == other.weeklyChallengeEnabled &&
          weeklyChallengeTime == other.weeklyChallengeTime &&
          thirtyDayChallengeEnabled == other.thirtyDayChallengeEnabled &&
          thirtyDayChallengeTime == other.thirtyDayChallengeTime &&
          quietHours == other.quietHours &&
          hasAskedPermission == other.hasAskedPermission &&
          hasShownFirstLaunchPrompt == other.hasShownFirstLaunchPrompt;

  @override
  int get hashCode => Object.hash(
    masterEnabled,
    dailyVocabEnabled,
    dailyVocabTime,
    reviewEnabled,
    reviewTime,
    speakingEnabled,
    speakingTime,
    streakEnabled,
    streakTime,
    weeklyChallengeEnabled,
    weeklyChallengeTime,
    thirtyDayChallengeEnabled,
    thirtyDayChallengeTime,
    quietHours,
    hasAskedPermission,
    hasShownFirstLaunchPrompt,
  );
}

/// Snapshot of real learning state used by [NotificationScheduler] to avoid
/// scheduling stale or irrelevant reminders.
class NotificationContextSnapshot {
  const NotificationContextSnapshot({
    this.isContextReady = true,
    this.dailyVocabCompletedCount = 0,
    this.dailyVocabTarget = 10,
    this.dailyVocabCompletedToday = false,
    this.dueReviewCount = 0,
    this.nextScheduledReviewAt,
    this.speakingCompletedToday = false,
    this.currentStreak = 0,
    this.streakQualifiedToday = false,
    this.weeklyChallengeTitle,
    this.weeklyChallengeCurrent = 0,
    this.weeklyChallengeTarget = 0,
    this.weeklyChallengeComplete = false,
    this.thirtyDayCompletedCount = 0,
    this.thirtyDayTarget = 30,
    this.thirtyDayCompletedToday = false,
    this.thirtyDayComplete = false,
  });

  /// `false` while initial async progress providers are still loading so
  /// startup reconciliation does not churn alarms with placeholder defaults.
  final bool isContextReady;
  final int dailyVocabCompletedCount;
  final int dailyVocabTarget;
  final bool dailyVocabCompletedToday;
  final int dueReviewCount;
  final DateTime? nextScheduledReviewAt;
  final bool speakingCompletedToday;
  final int currentStreak;
  final bool streakQualifiedToday;
  final String? weeklyChallengeTitle;
  final int weeklyChallengeCurrent;
  final int weeklyChallengeTarget;
  final bool weeklyChallengeComplete;
  final int thirtyDayCompletedCount;
  final int thirtyDayTarget;
  final bool thirtyDayCompletedToday;
  final bool thirtyDayComplete;

  bool get dailyLearningActivityCompletedToday =>
      dailyVocabCompletedToday || streakQualifiedToday;
}

/// Concrete scheduled reminder produced by [NotificationScheduler].
class PlannedNotification {
  const PlannedNotification({
    required this.category,
    required this.scheduledAt,
    required this.title,
    required this.body,
    required this.payloadRoute,
    this.repeatsDaily = false,
  });

  final NotificationCategory category;
  final DateTime scheduledAt;
  final String title;
  final String body;
  final String payloadRoute;
  final bool repeatsDaily;

  int get id => category.id;

  /// Deterministic signature including timezone name to detect travel / DST
  /// changes and avoid redundant platform rescheduling.
  String signatureForTimezone(String timezoneName) =>
      '$id|$timezoneName|${scheduledAt.toIso8601String()}|$title|$body|$payloadRoute|$repeatsDaily';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is PlannedNotification &&
          category == other.category &&
          scheduledAt == other.scheduledAt &&
          title == other.title &&
          body == other.body &&
          payloadRoute == other.payloadRoute &&
          repeatsDaily == other.repeatsDaily;

  @override
  int get hashCode => Object.hash(
    category,
    scheduledAt,
    title,
    body,
    payloadRoute,
    repeatsDaily,
  );
}
